import 'helpers/test_locale.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/utils/qris_helper.dart';
import 'package:au_reader/core/widgets/pop_panel.dart';
import 'package:au_reader/features/author/screens/author_pro_screen.dart';
import 'package:au_reader/features/reader/screens/wallet_screen.dart';

var topupOrderCreateCalls = 0;
var authorProOrderCreateCalls = 0;
Map<String, dynamic>? lastTopupRequest;

void main() {
  setUp(setIndonesianTestPreferences);
  setUp(() {
    topupOrderCreateCalls = 0;
    authorProOrderCreateCalls = 0;
    lastTopupRequest = null;
    ApiService.setClientForTesting(
      MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'POST' && path.endsWith('/reader/topup/create')) {
          topupOrderCreateCalls++;
          lastTopupRequest = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'message': 'created',
              'data': {
                'order_id': 'WALLET-TEST-1',
                'amount_idr': 15000,
                'payment_url': 'https://pay.example.test/legacy-order',
              },
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            path.endsWith('/author/pro/subscribe')) {
          authorProOrderCreateCalls++;
          return http.Response(
            jsonEncode({
              'success': true,
              'message': 'created',
              'data': {
                'order_id': 'PRO-TEST-1',
                'reference_code': 'PRO-TEST-1',
                'package_name': 'Paket Musiman',
                'total_transfer_idr': 75000,
              },
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        final Object data = path.endsWith('/author/pro/status')
            ? {
                'is_author_pro': false,
                'packages': [
                  {
                    'id': 'pro_1m',
                    'name': 'Paket Bulanan (1 Bulan)',
                    'duration_days': 30,
                    'price_idr': 29000,
                    'monthly_equivalent_idr': 29000,
                    'badge': 'FLEKSIBEL',
                  },
                  {
                    'id': 'pro_3m',
                    'name': 'Paket Musiman (3 Bulan)',
                    'duration_days': 90,
                    'price_idr': 75000,
                    'monthly_equivalent_idr': 25000,
                    'badge': 'HEMAT 14% • PALING LARIS',
                  },
                  {
                    'id': 'pro_12m',
                    'name': 'Paket Tahunan (12 Bulan)',
                    'duration_days': 365,
                    'price_idr': 249000,
                    'monthly_equivalent_idr': 20750,
                    'badge': 'HEMAT 28% • PRO CREATOR',
                  },
                  {
                    'id': 'pro_lifetime',
                    'name': 'Paket Lifetime (Selamanya)',
                    'duration_days': 36500,
                    'price_idr': 499000,
                    'monthly_equivalent_idr': 0,
                    'badge': 'SEKALI BAYAR SELAMANYA',
                    'is_lifetime': true,
                  },
                ],
              }
            : path.endsWith('/reader/topup/packages')
            ? [
                {
                  'id': 'pkg_100',
                  'name': 'Starter Pack',
                  'price_idr': 15000,
                  'coins': 100,
                  'bonus': 0,
                },
              ]
            : path.endsWith('/reader/topup/history')
            ? <Object>[]
            : <String, Object>{};
        return http.Response(
          jsonEncode({'success': true, 'message': 'ok', 'data': data}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  tearDown(() => ApiService.setClientForTesting(null));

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

    test(
      'Dynamic QRIS embeds Tag 54 automatic amount for Author Pro & Coin packages',
      () {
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
      },
    );

    test('Support email URI uses support@altverse.web.id', () {
      final uri = QrisHelper.buildSupportEmailUri(
        subject: 'Verifikasi QRIS himstore',
        body: 'Nominal Rp 75.000',
      );
      expect(uri.scheme, equals('mailto'));
      expect(uri.path, equals('support@altverse.web.id'));
      expect(uri.queryParameters['subject'], contains('himstore'));
    });

    test(
      'WhatsApp confirmation includes order details and asks for the same screenshot',
      () {
        final uri = QrisHelper.buildPaymentWhatsappUri(
          orderId: 'ORDER-123',
          itemLabel: 'Paket Musiman',
          amountIdr: 75000,
        );
        expect(uri.host, 'wa.me');
        expect(uri.path, '/6285755334065');
        expect(uri.queryParameters['text'], contains('ORDER-123'));
        expect(uri.queryParameters['text'], contains('Paket Musiman'));
        expect(uri.queryParameters['text'], contains('Rp 75.000'));
        expect(uri.queryParameters['text'], contains('screenshot yang sama'));
      },
    );

    test('Midtrans checkout URL is never treated as an uploaded proof', () {
      expect(
        QrisHelper.isUploadedProofUrl(
          'https://app.midtrans.com/snap/v2/vtweb/ORDER-123',
        ),
        isFalse,
      );
      expect(
        QrisHelper.isUploadedProofUrl(
          'https://img.altverse.web.id/proofs/receipt.png',
        ),
        isTrue,
      );
      expect(QrisHelper.isUploadedProofUrl('proofs/receipt.png'), isTrue);
    });

    testWidgets('WhatsApp confirmation requires a stored screenshot proof', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: Scaffold(
            body: QrisPaymentBottomSheet(
              key: ValueKey('midtrans-order'),
              title: 'Top-up',
              itemLabel: 'Starter Pack',
              amountIdr: 15000,
              orderOrRefId: 'ORDER-123',
              initialProofUrl:
                  'https://app.midtrans.com/snap/v2/vtweb/ORDER-123',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi via WhatsApp Admin'), findsOneWidget);
      expect(
        tester
            .widget<PopButton>(
              find.widgetWithText(PopButton, 'Konfirmasi via WhatsApp Admin'),
            )
            .onPressed,
        isNull,
      );

      await tester.pumpWidget(
        const MaterialApp(
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: Scaffold(
            body: QrisPaymentBottomSheet(
              key: ValueKey('uploaded-proof'),
              title: 'Top-up',
              itemLabel: 'Starter Pack',
              amountIdr: 15000,
              orderOrRefId: 'ORDER-123',
              initialProofUrl: 'proofs/receipt.png',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi via WhatsApp Admin'), findsOneWidget);
      expect(
        tester
            .widget<PopButton>(
              find.widgetWithText(PopButton, 'Konfirmasi via WhatsApp Admin'),
            )
            .onPressed,
        isNotNull,
      );
    });

    for (final viewport in [const Size(390, 844), const Size(320, 568)]) {
      testWidgets('payment footer stays visible at $viewport', (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          const MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            home: Scaffold(
              body: QrisPaymentBottomSheet(
                title: 'Top-Up Koin QRIS',
                itemLabel: 'Starter Pack',
                amountIdr: 15000,
                orderOrRefId: 'QC-FOOTER',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final upload = find.widgetWithText(PopButton, 'Kirim bukti transfer');
        final whatsapp = find.widgetWithText(PopButton, 'Konfirmasi via WhatsApp Admin');
        expect(upload, findsOneWidget);
        expect(whatsapp, findsOneWidget);
        expect(tester.getRect(upload).top, greaterThanOrEqualTo(0));
        expect(
          tester.getRect(whatsapp).bottom,
          lessThanOrEqualTo(viewport.height),
        );
        final total = find.byKey(const ValueKey('payment-header-total'));
        expect(total, findsOneWidget);
        expect(tester.getRect(total).top, greaterThanOrEqualTo(0));
        expect(
          tester.getRect(total).bottom,
          lessThanOrEqualTo(viewport.height),
        );
        expect(tester.getRect(total).right, lessThanOrEqualTo(viewport.width));
        expect(
          find.ancestor(
            of: upload,
            matching: find.byType(SingleChildScrollView),
          ),
          findsNothing,
        );
        expect(tester.widget<PopButton>(whatsapp).onPressed, isNull);
        final before = tester.getRect(upload);
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -450),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(upload), before);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('initial payment action opens the screenshot chooser', (
      tester,
    ) async {
      var chooserCalls = 0;
      const imagePicker = MethodChannel('plugins.flutter.io/image_picker');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(imagePicker, (call) async {
            if (call.method == 'pickImage') chooserCalls++;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(imagePicker, null),
      );
      await tester.pumpWidget(
        const MaterialApp(
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: Scaffold(
            body: QrisPaymentBottomSheet(
              title: 'Top-Up Koin QRIS',
              itemLabel: 'Starter Pack',
              amountIdr: 15000,
              orderOrRefId: 'QC-CHOOSER',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopButton, 'Kirim bukti transfer'));
      await tester.pumpAndSettle();
      expect(chooserCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'replacement selection preserves the stored proof and WhatsApp access',
      (tester) async {
        const picker = MethodChannel('plugins.flutter.io/image_picker');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              picker,
              (call) async => call.method == 'pickImage'
                  ? File('assets/images/qris_himstore.jpg').absolute.path
                  : null,
            );
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(picker, null),
        );
        await tester.pumpWidget(
          const MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            home: Scaffold(
              body: QrisPaymentBottomSheet(
                title: 'Top-Up',
                itemLabel: 'Starter',
                amountIdr: 15000,
                orderOrRefId: 'QC-REPLACE',
                initialProofUrl: 'proofs/current.png',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Mengirim bukti baru akan mengganti bukti sebelumnya untuk pesanan ini.',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.widgetWithText(PopButton, 'Ganti bukti transfer'),
        );
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(PopButton, 'Kirim bukti pengganti'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<PopButton>(
                find.widgetWithText(PopButton, 'Konfirmasi via WhatsApp Admin'),
              )
              .onPressed,
          isNotNull,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'AuthorProScreen updates selected package price before opening QRIS',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: AuthorProScreen()));
        await tester.pumpAndSettle();

        // Default package is pro_3m (Rp 75.000); QRIS appears only after Pay.
        expect(find.text('Paket Musiman (3 Bulan)'), findsWidgets);
        expect(find.text('Rp 75.000'), findsWidgets);
        expect(find.textContaining('ID1026562324149'), findsNothing);
        expect(find.textContaining('Hemat 14%'.toUpperCase()), findsWidgets);

        // Tap Paket Bulanan (1 Bulan) -> Rp 29.000
        await tester.tap(find.text('Paket Bulanan (1 Bulan)'));
        await tester.pumpAndSettle();

        expect(find.text('Rp 29.000'), findsWidgets);
        expect(find.textContaining('ID1026562324149'), findsNothing);

        // Tap Paket Tahunan (12 Bulan) -> Rp 249.000
        await tester.tap(find.text('Paket Tahunan (12 Bulan)'));
        await tester.pumpAndSettle();

        expect(find.text('Rp 249.000'), findsWidgets);
        expect(find.textContaining('ID1026562324149'), findsNothing);
      },
    );

    testWidgets(
      'AuthorProScreen asks for package confirmation before creating an order',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: AuthorProScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Lanjut Bayar'));
        await tester.pumpAndSettle();

        expect(find.text('Konfirmasi paket Author Pro'), findsOneWidget);
        expect(
          find.textContaining('Order pembayaran akan dibuat'),
          findsOneWidget,
        );
        await tester.tap(find.text('Kembali'));
        await tester.pumpAndSettle();

        expect(find.text('Konfirmasi paket Author Pro'), findsNothing);
        expect(find.textContaining('ID1026562324149'), findsNothing);
        expect(authorProOrderCreateCalls, 0);
      },
    );

    testWidgets('Wallet top-up cancellation does not open a payment sheet', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: const MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            home: WalletScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Bayar via QRIS'));
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi top-up'), findsOneWidget);
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('Konfirmasi top-up'), findsNothing);
      expect(find.textContaining('ID1026562324149'), findsNothing);
      expect(topupOrderCreateCalls, 0);
    });

    testWidgets(
      'Wallet requests manual QRIS and opens proof popup after confirmation',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => AuthProvider(),
            child: const MaterialApp(
              locale: indonesianTestLocale,
              supportedLocales: testSupportedLocales,
              localizationsDelegates: testLocalizationsDelegates,
              home: WalletScreen()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Bayar via QRIS'));
        await tester.pumpAndSettle();
        expect(topupOrderCreateCalls, 0);

        await tester.tap(find.widgetWithText(FilledButton, 'Lanjut Bayar'));
        await tester.pumpAndSettle();

        expect(topupOrderCreateCalls, 1);
        expect(lastTopupRequest?['payment_method'], 'manual_qris');
        expect(find.byType(QrisPaymentBottomSheet), findsOneWidget);
        expect(find.text('Konfirmasi via WhatsApp Admin'), findsOneWidget);
        expect(find.textContaining('WALLET-TEST-1'), findsOneWidget);
        expect(find.text('Pembayaran QRIS'), findsOneWidget);
      },
    );

    testWidgets('Author Pro creates an order only after confirmation', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        home: AuthorProScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjut Bayar'));
      await tester.pumpAndSettle();
      expect(authorProOrderCreateCalls, 0);

      await tester.tap(find.widgetWithText(FilledButton, 'Lanjut Bayar'));
      await tester.pumpAndSettle();

      expect(authorProOrderCreateCalls, 1);
      expect(find.textContaining('PRO-TEST-1'), findsWidgets);
      expect(find.text('Pembayaran QRIS'), findsOneWidget);
    });

    testWidgets(
      'AuthorProPaywall.showGate displays lock modal and navigates to AuthorProScreen',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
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
      },
    );

    test(
      'Cloudflare R2 public URL resolver maps relative keys and r2:// refs to online CDN URL',
      () {
        expect(
          ApiService.getImageUrl('episodes/sample-page.jpg'),
          equals('https://img.altverse.web.id/episodes/sample-page.jpg'),
        );
        expect(
          ApiService.getImageUrl('r2://au-modern/episodes/ep-1.json'),
          equals('https://img.altverse.web.id/au-modern/episodes/ep-1.json'),
        );
        expect(
          ApiService.getImageUrl(
            'http://10.0.2.2:8080/images/covers/cover1.png',
          ),
          equals('https://img.altverse.web.id/covers/cover1.png'),
        );
      },
    );
  });
}
