import 'helpers/test_locale.dart';
import 'package:au_reader/core/utils/qris_helper.dart';
import 'package:au_reader/core/widgets/pop_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(setIndonesianTestPreferences);
  test(
    'deadline parses RFC3339, counts absolute time and never becomes negative',
    () {
      final deadline = QrisHelper.paymentDeadline('2026-11-21T12:00:00+07:00')!;
      expect(deadline, DateTime.utc(2026, 11, 21, 5));
      expect(
        QrisHelper.paymentCountdown(
          deadline,
          DateTime.utc(2026, 11, 21, 3, 58, 57),
        ),
        '01:01:03',
      );
      expect(
        QrisHelper.paymentCountdown(deadline, DateTime.utc(2026, 11, 21, 6)),
        '00:00:00',
      );
      expect(QrisHelper.paymentDeadline('not-a-date'), isNull);
    },
  );

  testWidgets(
    'active deadline visible; expired order hides QR but preserves proof and WhatsApp',
    (tester) async {
      final deadline = DateTime.now().add(const Duration(hours: 1));
      Widget sheet(DateTime expiresAt) => MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        home: Scaffold(
          body: QrisPaymentBottomSheet(
            title: 'Top-Up Koin',
            itemLabel: '100 koin',
            amountIdr: 15000,
            orderOrRefId: 'QC-DEADLINE',
            expiresAt: expiresAt,
            initialProofUrl: 'proofs/saved.png',
          ),
        ),
      );
      await tester.pumpWidget(sheet(deadline));
      await tester.pump();
      expect(find.byKey(const ValueKey('payment-countdown')), findsOneWidget);
      expect(find.textContaining('Sisa waktu'), findsOneWidget);
      expect(find.byType(QrisDynamicCard), findsOneWidget);
      // Same order, new absolute deadline snapshot. Resume must recalculate instead of restarting 24h.
      await tester.pumpWidget(
        sheet(DateTime.now().subtract(const Duration(minutes: 1))),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.textContaining('Waktu pembayaran berakhir.'), findsOneWidget);
      expect(find.byType(QrisDynamicCard), findsNothing);
      expect(
        tester
            .widget<PopButton>(
              find.widgetWithText(PopButton, 'Ganti bukti transfer'),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<PopButton>(
              find.widgetWithText(PopButton, 'Konfirmasi via WhatsApp Admin'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
