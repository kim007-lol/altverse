import 'helpers/test_locale.dart';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/gamification/screens/daily_reward_screen.dart';
import 'package:au_reader/features/gamification/screens/tier_benefit_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(setIndonesianTestPreferences);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.invalid/api/v1'),
  );
  tearDown(() => ApiService.setClientForTesting(null));

  for (final kind in ['tier', 'daily']) {
    const retryLabel = 'Coba Lagi';
    final dailyBodyTitle = find.descendant(
      of: find.byType(SingleChildScrollView),
      matching: find.text('Absen Harian'),
    );
    testWidgets(
      '$kind empty success cannot invent a tier or daily claim state',
      (tester) async {
        ApiService.setClientForTesting(
          MockClient(
            (request) async =>
                http.Response(jsonEncode({'success': true, 'data': {}}), 200),
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            home: kind == 'tier'
                ? const TierBenefitScreen()
                : const DailyRewardScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(retryLabel), findsOneWidget);
        expect(find.text('Tier Bronze'), findsNothing);
        expect(dailyBodyTitle, findsNothing);
      },
    );
    testWidgets(
      '$kind initial failure ends loading and retry restores server content',
      (tester) async {
        var calls = 0;
        var mutations = 0;
        ApiService.setClientForTesting(
          MockClient((request) async {
            if (request.method != 'GET') mutations++;
            calls++;
            if (calls <= 2) {
              return http.Response(
                jsonEncode({'success': false, 'message': 'fixture outage'}),
                503,
              );
            }
            final data = kind == 'tier'
                ? {
                    'current_tier': 'silver',
                    'current_benefits': <String>[],
                    'all_benefits': {},
                    'progress': {},
                  }
                : {
                    'level': 7,
                    'exp_points': 10,
                    'coins': 20,
                    'streak': 2,
                    'claimed_today': true,
                    'week_days': [],
                  };
            return http.Response(
              jsonEncode({'success': true, 'data': data}),
              200,
            );
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            home: kind == 'tier'
                ? const TierBenefitScreen()
                : const DailyRewardScreen(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text(retryLabel), findsOneWidget);
        expect(find.text('Tier Bronze'), findsNothing);
        expect(dailyBodyTitle, findsNothing);
        expect(
          mutations,
          0,
          reason: 'an unavailable daily status must never trigger a claim',
        );
        await tester.tap(find.text(retryLabel));
        await tester.pumpAndSettle();
        expect(calls, 3);
        expect(find.text(retryLabel), findsNothing);
        expect(
          kind == 'tier' ? find.text('Tier Silver') : dailyBodyTitle,
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(mutations, 0);
      },
    );
  }
}
