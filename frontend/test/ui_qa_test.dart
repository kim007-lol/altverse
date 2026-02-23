import 'helpers/test_locale.dart';
import 'dart:io';

import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/core/widgets/pop_panel.dart';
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
  setUp(setIndonesianTestPreferences);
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

  test('kode sumber tidak mengandung em dash', () {
    final offenders = <String>[];
    final roots = <String>['lib', 'test'];
    for (final sibling in const ['../backend_golang', '../web_app', '../web_admin']) {
      if (Directory(sibling).existsSync()) {
        roots.add(sibling);
      }
    }
    const extensions = <String>{'.dart', '.go', '.sql', '.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs'};
    for (final root in roots) {
      for (final entity in Directory(root).listSync(recursive: true)) {
        if (entity is! File) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.contains('/node_modules/') ||
            normalized.contains('/.next/') ||
            normalized.contains('/.dart_tool/') ||
            normalized.contains('/build/') ||
            normalized.contains('/bin/')) {
          continue;
        }
        if (!extensions.any((ext) => normalized.endsWith(ext))) continue;
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].runes.contains(0x2014)) {
            offenders.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: 'Em dash ditemukan:\n${offenders.join('\n')}');
  });

  group('Onboarding flow', () {
    Future<GoRouter> pumpOnboarding(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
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
          locale: indonesianTestLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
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

  group('Default theme & button palette', () {
    testWidgets(
      'AuthProvider default menggunakan cream + coklat Caramel Roast, bukan ungu',
      (tester) async {
        SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
        final auth = AuthProvider();
        await tester.pump();

        const expectedBrown = Color(0xFF9E673B);
        const expectedCream = Color(0xFFFAF0E6);
        const legacyPurple = Color(0xFF8B5CF6);

        expect(auth.designPreset, AppThemePreset.popPanel);
        expect(auth.primaryColor, expectedBrown);
        expect(auth.primaryColor, isNot(legacyPurple));

        final lightTheme = AppTheme.buildTheme(
          preset: auth.designPreset,
          brightness: Brightness.light,
          accent: auth.primaryColor,
        );
        expect(lightTheme.scaffoldBackgroundColor, expectedCream);
        expect(lightTheme.colorScheme.primary, expectedBrown);
        expect(
          lightTheme.elevatedButtonTheme.style?.backgroundColor?.resolve({}),
          expectedBrown,
        );
        expect(
          lightTheme.filledButtonTheme.style?.backgroundColor?.resolve({}),
          expectedBrown,
        );

        await tester.pumpWidget(
          MaterialApp(
            locale: indonesianTestLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
            theme: lightTheme,
            home: const OnboardingScreen(),
          ),
        );
        await tester.pumpAndSettle();

        final nextBtnContainer = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.widgetWithText(PopButton, 'Lanjutkan'),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final nextBtnDecoration = nextBtnContainer.decoration as BoxDecoration;
        expect(nextBtnDecoration.color, expectedBrown);
      },
    );

    testWidgets(
      'PopPageHeader unifies heading font family, size, and padding across screens, and HomeScreen omits duplicate search bar',
      (tester) async {
        for (final preset in AppThemePreset.values) {
          final theme = AppTheme.buildTheme(
            preset: preset,
            brightness: Brightness.light,
          );
          final tokens = theme.extension<AppThemeTokens>()!;
          expect(tokens.fontFamily, 'PlusJakartaSans');

          await tester.pumpWidget(
            MaterialApp(
              locale: indonesianTestLocale,
              supportedLocales: testSupportedLocales,
              localizationsDelegates: testLocalizationsDelegates,
              theme: theme,
              home: const Scaffold(
                body: PopPageHeader(
                  title: 'Home',
                  subtitle: 'Find your next favorite AU story',
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final titleText = tester.widget<Text>(find.text('Home'));
          expect(titleText.style?.fontFamily, tokens.displayFamily);
          expect(titleText.style?.fontSize, PopPageHeader.titleSize);
          expect(titleText.style?.fontWeight, FontWeight.w800);

          final headerPadding = tester.widget<Padding>(
            find.ancestor(
              of: find.text('Home'),
              matching: find.byType(Padding),
            ).first,
          );
          expect(headerPadding.padding, PopPageHeader.padding);
        }

        final homeSource = File('lib/features/reader/screens/home_screen.dart').readAsStringSync();
        expect(homeSource.contains("title: 'Home'"), isTrue);
        expect(homeSource.contains('_buildSearchBar'), isFalse);
        expect(homeSource.contains('Search series, authors, genres...'), isFalse);
      },
    );
  });
}
