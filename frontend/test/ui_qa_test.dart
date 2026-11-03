import 'dart:io';

import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/auth/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Aturan proyek: dilarang memakai emoji di UI. Gunakan `Icons.*` bawaan Flutter.
/// Tes ini memindai seluruh `lib/` dan gagal bila ada karakter emoji.
bool _isEmoji(int cp) =>
    cp >= 0x1F000 || // emoji & pictograph (surrogate pair)
    (cp >= 0x2600 && cp <= 0x27BF) || // misc symbols & dingbats (termasuk bintang/centang)
    (cp >= 0x2B00 && cp <= 0x2BFF) || // simbol bintang besar dkk
    cp == 0xFE0F || // variation selector emoji
    cp == 0x200D; // zero width joiner

void main() {
  test('lib/ tidak mengandung emoji', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].runes.any(_isEmoji)) {
          offenders.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: 'Emoji ditemukan:\n${offenders.join('\n')}');
  });

  group('Onboarding flow', () {
    Future<GoRouter> pumpOnboarding(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final router = GoRouter(
        initialLocation: '/onboarding',
        routes: [
          GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
          GoRoute(path: '/login', builder: (_, _) => const Scaffold(body: Text('LOGIN_PAGE'))),
          GoRoute(path: '/register', builder: (_, _) => const Scaffold(body: Text('REGISTER_PAGE'))),
        ],
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.buildTheme(
            preset: AppThemePreset.popPanel,
            brightness: Brightness.light,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('Lewati membawa pengguna ke Login dan menandai onboarding selesai', (tester) async {
      await pumpOnboarding(tester);
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
      expect(find.text('LOGIN_PAGE'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('onboarding_completed'), isTrue);
    });

    testWidgets('Selesaikan 3 slide lalu Mulai Petualangan membawa ke Register', (tester) async {
      await pumpOnboarding(tester);
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(find.text('Mulai Petualangan'), findsOneWidget);
      await tester.tap(find.text('Mulai Petualangan'));
      await tester.pumpAndSettle();
      expect(find.text('REGISTER_PAGE'), findsOneWidget);
    });

    testWidgets('Slide terakhir menyediakan jalur Login untuk pengguna lama', (tester) async {
      await pumpOnboarding(tester);
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sudah punya akun? Login'));
      await tester.pumpAndSettle();
      expect(find.text('LOGIN_PAGE'), findsOneWidget);
    });

    testWidgets('Interaksi slide 1: genre dapat dipilih dan counter berubah', (tester) async {
      await pumpOnboarding(tester);
      expect(find.text('2 Terpilih'.toUpperCase()), findsOneWidget);
      await tester.tap(find.text('Action'));
      await tester.pump();
      expect(find.text('3 Terpilih'.toUpperCase()), findsOneWidget);
    });
  });
}
