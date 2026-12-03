import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/shared/widgets/tiktok_profile_banner_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Profile banner data parsing helpers', () {
    test('parseBannerBool handles bool, num, string, and null safely', () {
      expect(parseBannerBool(true), isTrue);
      expect(parseBannerBool(1), isTrue);
      expect(parseBannerBool('true'), isTrue);
      expect(parseBannerBool('1'), isTrue);
      expect(parseBannerBool(false), isFalse);
      expect(parseBannerBool(0), isFalse);
      expect(parseBannerBool('false'), isFalse);
      expect(parseBannerBool(null), isFalse);
    });

    test('parseBannerInt handles int, double, numeric string, and invalid values', () {
      expect(parseBannerInt(5), 5);
      expect(parseBannerInt(12.0), 12);
      expect(parseBannerInt('42'), 42);
      expect(parseBannerInt('bad', fallback: 5), 5);
      expect(parseBannerInt(null, fallback: 1), 1);
    });

    test('cleanProfileHandle rejects empty, placeholder, and spaced names', () {
      expect(cleanProfileHandle('air_druid'), 'air_druid');
      expect(cleanProfileHandle('@air_druid'), 'air_druid');
      expect(cleanProfileHandle('Air Druid'), '');
      expect(cleanProfileHandle('user'), '');
      expect(cleanProfileHandle('  '), '');
      expect(cleanProfileHandle(null), '');
    });
  });

  group('TikTokProfileBannerHeader widget layout', () {
    Widget buildHarness({
      required ThemeData theme,
      required Widget child,
    }) {
      return MaterialApp(
        theme: theme,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 800)),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );
    }

    testWidgets('renders unlocked self banner controls without overflow on 360px Dark theme', (tester) async {
      await tester.pumpWidget(
        buildHarness(
          theme: AppTheme.buildTheme(
            preset: AppThemePreset.midnightInk,
            brightness: Brightness.dark,
          ),
          child: TikTokProfileBannerHeader(
            bannerUrl: '',
            avatarUrl: '',
            displayName: 'Very Long Author Pen Name That Wraps Cleanly',
            handle: 'long_author_handle',
            isSelf: true,
            canCustomizeBanner: true,
            onEditBannerTap: () {},
            stats: const [
              ProfileHeroStatItem(value: '1.2K', label: 'Followers'),
              ProfileHeroStatItem(value: '14', label: 'Series'),
              ProfileHeroStatItem(value: '89.5K', label: 'Views', accent: true),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('@long_author_handle'), findsOneWidget);
      expect(find.text('Add Banner'), findsOneWidget);
      expect(find.text('1.2K'), findsOneWidget);
    });

    testWidgets('renders locked banner badge on Light theme and hides edit controls for visitors', (tester) async {
      await tester.pumpWidget(
        buildHarness(
          theme: AppTheme.buildTheme(
            preset: AppThemePreset.popPanel,
            brightness: Brightness.light,
          ),
          child: TikTokProfileBannerHeader(
            bannerUrl: '',
            avatarUrl: '',
            displayName: 'Air Druid',
            handle: 'Air Druid',
            isSelf: true,
            canCustomizeBanner: false,
            lockBadgeLabel: 'Lv.5',
            onLockedBannerTap: () {},
            stats: const [
              ProfileHeroStatItem(value: '3', label: 'Following'),
              ProfileHeroStatItem(value: '250', label: 'XP', accent: true),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Spaced display name must NOT render as @Air Druid
      expect(find.text('@Air Druid'), findsNothing);
      expect(find.text('Banner • Lv.5'), findsOneWidget);

      // Visitor mode hides all banner edit/lock controls
      await tester.pumpWidget(
        buildHarness(
          theme: AppTheme.buildTheme(
            preset: AppThemePreset.popPanel,
            brightness: Brightness.light,
          ),
          child: const TikTokProfileBannerHeader(
            bannerUrl: '',
            avatarUrl: '',
            displayName: 'Air Druid',
            handle: 'air_druid',
            isSelf: false,
            canCustomizeBanner: false,
            lockBadgeLabel: 'Lv.5',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Banner • Lv.5'), findsNothing);
      expect(find.text('Add Banner'), findsNothing);
      expect(find.text('@air_druid'), findsOneWidget);
    });
  });
}
