import 'helpers/test_locale.dart';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/utils/qris_helper.dart';
import 'package:au_reader/features/reader/screens/wallet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReaderAuth extends AuthProvider {
  @override
  Map<String, dynamic> get user => {'id': 17, 'role': 'reader', 'coins': 245};
}

void main() {
  setUp(setIndonesianTestPreferences);
  setUp(() {
    SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.invalid/api/v1');
  });
  tearDown(() => ApiService.setClientForTesting(null));

  for (final nullCatalog in [false, true]) {
    testWidgets(
      '${nullCatalog ? 'null' : '503'} catalog preserves balance and pending payment proof access',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1080, 2600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var newOrders = 0;
        ApiService.setClientForTesting(
          MockClient((request) async {
            if (request.method != 'GET') {
              newOrders++;
              return http.Response(jsonEncode({'success': false}), 500);
            }
            if (request.url.path.endsWith('/reader/topup/packages')) {
              return http.Response(
                jsonEncode({
                  'success': nullCatalog,
                  'data': null,
                  'message': 'catalog unavailable',
                }),
                nullCatalog ? 200 : 503,
              );
            }
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {
                    'order_id': 'WAITING-TEST-1',
                    'status': 'pending',
                    'coins': 100,
                    'amount_idr': 15000,
                  },
                ],
              }),
              200,
            );
          }),
        );
        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _ReaderAuth(),
            child: const MaterialApp(
              locale: indonesianTestLocale,
              supportedLocales: testSupportedLocales,
              localizationsDelegates: testLocalizationsDelegates,
              home: WalletScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();

        expect(find.text('245'), findsOneWidget);
        expect(find.text('Paket top-up belum dapat dimuat.'), findsOneWidget);
        expect(find.text('Lanjut Bayar QRIS'), findsNothing);
        expect(newOrders, 0);
        final order = find.textContaining('WAITING-TEST-1');
        await tester.ensureVisible(order);
        await tester.tap(order);
        await tester.pumpAndSettle();

        final sheet = tester.widget<QrisPaymentBottomSheet>(
          find.byType(QrisPaymentBottomSheet),
        );
        expect(sheet.orderOrRefId, 'WAITING-TEST-1');
        expect(sheet.amountIdr, 15000);
        expect(find.text('Kirim bukti transfer'), findsOneWidget);
        expect(newOrders, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
