import 'dart:convert';
import 'dart:math' as math;

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/screens/classic_studio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _title = 'Bab pertama dengan judul yang panjang';

double _contrast(Color foreground, Color background) {
  final ink = Color.alphaBlend(foreground, background).computeLuminance();
  final surface = background.computeLuminance();
  return (math.max(ink, surface) + .05) / (math.min(ink, surface) + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final family in <String, List<String>>{
      'PlusJakartaSans': [
        'PlusJakartaSans-Regular.ttf',
        'PlusJakartaSans-Bold.ttf',
      ],
      'BricolageGrotesque': ['BricolageGrotesque-Bold.ttf'],
    }.entries) {
      final loader = FontLoader(family.key);
      for (final file in family.value) {
        loader.addFont(rootBundle.load('assets/fonts/$file'));
      }
      await loader.load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=https://studio-fixture.test/api/v1',
    );
    ApiService.setClientForTesting(
      MockClient((request) async {
        final payload = request.url.path.endsWith('/classic-templates')
            ? {'templates': <Object>[]}
            : {
                'classic_aspect_ratio': '4:5',
                'panels': [
                  {
                    'panel_uid': 'qc-panel',
                    'mode': 'chat',
                    'skin': 'imessage',
                    'aspect_ratio': '4:5',
                    'doc_json': {
                      'messages': <Object>[],
                      'statusBar': {
                        'time': '21:47',
                        'battery': 78,
                        'carrier': 'LTE',
                      },
                    },
                  },
                ],
              };
        return http.Response(
          jsonEncode({'success': true, 'data': payload}),
          200,
        );
      }),
    );
  });

  tearDown(() {
    ApiService.setClientForTesting(null);
    dotenv.clean();
  });

  Future<void> mount(
    WidgetTester tester,
    Brightness brightness,
    double width,
  ) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          preset: AppThemePreset.popPanel,
          brightness: brightness,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: const EdgeInsets.only(top: 28, bottom: 16),
            viewPadding: const EdgeInsets.only(top: 28, bottom: 16),
            textScaler: TextScaler.linear(width == 320 ? 1.3 : 1),
          ),
          child: child!,
        ),
        home: const Scaffold(),
        initialRoute: '/studio',
        routes: {
          '/studio': (_) => const ClassicStudioScreen(
            seriesId: 1,
            episodeId: 2,
            episodeTitle: _title,
          ),
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    for (final width in [320.0, 390.0]) {
      testWidgets(
        '${brightness.name} ${width.toInt()}px keeps studio actions within the toolbar',
        (tester) async {
          await mount(tester, brightness, width);
          final toolbar = tester.getRect(find.byType(AppBar));
          final title = tester.getRect(find.text(_title));
          expect(title.width, greaterThan(32));
          expect(title.top, greaterThanOrEqualTo(28));
          expect(find.byType(BackButton).hitTestable(), findsOneWidget);
          for (final label in ['Simpan', 'Publish']) {
            final action = find.widgetWithText(TextButton, label);
            expect(action.hitTestable(), findsOneWidget);
            final rect = tester.getRect(action);
            expect(rect.top, greaterThanOrEqualTo(title.bottom));
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(rect.right, lessThanOrEqualTo(toolbar.right));
          }
          expect(tester.takeException(), isNull);
          await tester.tap(find.byTooltip('Menu Lanjutan'));
          await tester.pumpAndSettle();
          for (final tool in [
            'Tempel outline',
            'QC Carousel Pembaca',
            'Pratinjau Pembaca',
          ]) {
            expect(find.text(tool).hitTestable(), findsOneWidget);
          }
        },
      );

      testWidgets(
        '${brightness.name} ${width.toInt()}px studio fields resolve readable colors',
        (tester) async {
          await mount(tester, brightness, width);
          final scroll = find.byType(Scrollable).first;
          final ratio = find.widgetWithText(
            DropdownButtonFormField<String>,
            'Kunci Rasio Episode',
          );
          await tester.scrollUntilVisible(ratio, 220, scrollable: scroll);
          await tester.pumpAndSettle();
          final fields = [
            for (final label in [
              'Kunci Rasio Episode',
              'Area Pesan',
              'Jaringan',
              'Sinyal',
              'Jam (21:47)',
              'Operator',
              'Bat %',
            ])
              find.widgetWithText(InputDecorator, label),
          ];
          for (final field in fields) {
            final decorator = tester.widget<InputDecorator>(field);
            final theme = Theme.of(tester.element(field));
            final decoration = decorator.decoration.applyDefaults(
              theme.inputDecorationTheme,
            );
            final background = decoration.fillColor!;
            expect(decoration.filled, isTrue);
            expect(
              _contrast(decoration.labelStyle!.color!, background),
              greaterThanOrEqualTo(4.5),
            );
            final edit = find.descendant(
              of: field,
              matching: find.byType(EditableText),
            );
            final foreground = edit.evaluate().isNotEmpty
                ? tester.widget<EditableText>(edit).style.color
                : tester
                      .widget<DropdownButton>(
                        find.ancestor(
                          of: field,
                          matching: find.byWidgetPredicate(
                            (widget) => widget is DropdownButton,
                          ),
                        ),
                      )
                      .style
                      ?.color;
            expect(
              _contrast(foreground!, background),
              greaterThanOrEqualTo(4.5),
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
