import 'package:au_reader/core/l10n/app_strings.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/screens/modern_studio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'modern_canonical_studio_test.dart' show FakeModernApi, fixture;

const _title = 'Perjalanan pulang setelah kereta terakhir berhenti';

void main() {
  setUpAll(() async {
    for (final entry in <String, String>{
      'PlusJakartaSans': 'PlusJakartaSans-Regular.ttf',
      'BricolageGrotesque': 'BricolageGrotesque-Bold.ttf',
    }.entries) {
      final loader = FontLoader(entry.key)
        ..addFont(rootBundle.load('assets/fonts/${entry.value}'));
      await loader.load();
    }
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final brightness in Brightness.values) {
    testWidgets(
      'Modern Studio toolbar and editor remain usable in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewInsets);
        final api = FakeModernApi(fixture());
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.buildTheme(
              preset: AppThemePreset.popPanel,
              brightness: brightness,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Episode')),
              ),
            ),
          ),
        );
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).last,
        );
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => ModernStudioScreen(
              seriesId: 1,
              episodeId: 8,
              episodeTitle: _title,
              api: api,
              accountId: 'author',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final title = find.text(_title).first;
        final titleRect = tester.getRect(title);
        expect(titleRect.top, greaterThanOrEqualTo(24));
        expect(titleRect.width, greaterThanOrEqualTo(112));
        expect(tester.takeException(), isNull);

        final field = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == 'Judul cerita',
        );
        await tester.ensureVisible(field);
        final editable = tester.widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        );
        final decoration = tester
            .widget<InputDecorator>(
              find.descendant(of: field, matching: find.byType(InputDecorator)),
            )
            .decoration;
        final l1 = editable.style.color!.computeLuminance();
        final l2 = decoration.fillColor!.computeLuminance();
        final contrast = l1 >= l2
            ? (l1 + .05) / (l2 + .05)
            : (l2 + .05) / (l1 + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));

        await tester.enterText(field, 'Judul baru');
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'dirty state');
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Simpan draf').hitTestable());
        await tester.pumpAndSettle();
        expect(api.saved?['phone']['meta']['title'], 'Judul baru');
        expect(tester.takeException(), isNull, reason: 'saved state');

        await tester.tap(
          find
              .byTooltip(
                AppStrings.current.tr('Test read', 'Coba baca'),
              )
              .hitTestable(),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 3);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('BYPASS PIN').hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Notes'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('3. Tulis cerita'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('3. Tulis cerita').hitTestable());
        await tester.pumpAndSettle();
        expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
        expect(find.text('TEST RIG'), findsNothing);
        await tester.ensureVisible(find.byKey(const Key('modern_add_scene')));
        expect(find.byKey(const Key('modern_add_scene')).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
