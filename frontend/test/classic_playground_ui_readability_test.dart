import 'dart:math' as math;

import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/studio/classic_playground_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

double contrastRatio(Color foreground, Color background) {
  final ink = Color.alphaBlend(foreground, background).computeLuminance();
  final surface = background.computeLuminance();
  return (math.max(ink, surface) + .05) / (math.min(ink, surface) + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final family in {
      'PlusJakartaSans': 'PlusJakartaSans-Regular.ttf',
      'BricolageGrotesque': 'BricolageGrotesque-ExtraBold.ttf',
      'SpaceGrotesk': 'SpaceGrotesk-Bold.ttf',
    }.entries) {
      await (FontLoader(
        family.key,
      )..addFont(rootBundle.load('assets/fonts/${family.value}'))).load();
    }
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in [320.0, 390.0]) {
    testWidgets('Playground input and toolbar text remain readable at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = AuthProvider();
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            theme: AppTheme.buildTheme(
              preset: AppThemePreset.popPanel,
              brightness: Brightness.light,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.3 : 1)),
              child: child!,
            ),
            home: const ClassicPlaygroundScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleField = find.widgetWithText(TextField, 'Judul Draft AU');
      final titleInput = tester.widget<InputDecorator>(
        find.descendant(of: titleField, matching: find.byType(InputDecorator)),
      );
      final titleValue = tester.widget<EditableText>(
        find.descendant(of: titleField, matching: find.byType(EditableText)),
      );
      expect(
        contrastRatio(
          titleValue.style.color!,
          titleInput.decoration.fillColor!,
        ),
        greaterThanOrEqualTo(4.5),
        reason: 'The draft title must be readable on the actual input fill.',
      );

      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final title = find.text('AU Classic Playground');
      final titleContext = tester.element(title);
      final titleColor = DefaultTextStyle.of(titleContext).style.color!;
      expect(
        contrastRatio(titleColor, appBar.backgroundColor!),
        greaterThan(4.5),
      );
      expect(tester.getSize(title).width, greaterThan(100));
      expect(tester.takeException(), isNull);
    });
  }
}
