import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/studio/classic_backup_restore_sheet.dart';
import 'package:au_reader/features/author/studio/classic_fase3_ecosystem_logic.dart';
import 'package:au_reader/features/author/studio/classic_scene_outline_panel.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:au_reader/features/author/widgets/unified_cast_import_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_locale.dart';

Widget _wrapIndonesian(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    locale: indonesianTestLocale,
    supportedLocales: testSupportedLocales,
    localizationsDelegates: testLocalizationsDelegates,
    theme: theme ??
        AppTheme.buildTheme(
          preset: AppThemePreset.popPanel,
          brightness: Brightness.light,
        ),
    home: Scaffold(body: child),
  );
}

void main() {
  setUp(setIndonesianTestPreferences);

  group('Fase 3 pure logic', () {
    test('normalizeOutlineItems enforces 30-item cap and unique IDs', () {
      final raw = [
        for (var i = 0; i < 40; i++)
          {
            'id': 'dup',
            'title': 'Adegan ${i + 1}',
            'summary': 'Ringkasan ${i + 1}',
            'target_skin': i.isEven ? 'whatsapp' : 'narration',
            'done': i % 3 == 0,
          },
      ];
      final normalized = normalizeOutlineItems(raw);
      expect(normalized.length, kClassicOutlineMaxItems);
      expect(normalized.map((e) => e.id).toSet().length, kClassicOutlineMaxItems);
      expect(normalized.first.title, 'Adegan 1');
    });

    test('computeOutlineProgress calculates completed ratio accurately', () {
      const empty = <ClassicOutlineItem>[];
      expect(computeOutlineProgress(empty).total, 0);
      expect(computeOutlineProgress(empty).ratio, 0.0);

      const items = [
        ClassicOutlineItem(id: '1', title: 'Satu', done: true),
        ClassicOutlineItem(id: '2', title: 'Dua', done: false),
        ClassicOutlineItem(id: '3', title: 'Tiga', done: true),
        ClassicOutlineItem(id: '4', title: 'Empat', done: false),
      ];
      final progress = computeOutlineProgress(items);
      expect(progress.completed, 2);
      expect(progress.total, 4);
      expect(progress.ratio, closeTo(0.5, 0.001));
    });

    test('buildScriptSkeletonFromOutline uses cast POV and separates scenes', () {
      const cast = [
        ClassicCastMember(
          charKey: 'c_aru',
          displayName: 'Aru',
          isProtagonist: true,
        ),
        ClassicCastMember(
          charKey: 'c_kalu',
          displayName: 'Kalu',
          isProtagonist: false,
        ),
      ];
      const items = [
        ClassicOutlineItem(
          id: '1',
          title: 'Hujan di gerbang kampus',
          summary: 'Aru menunggu di halte sendirian.',
          targetSkin: 'narration',
        ),
        ClassicOutlineItem(
          id: '2',
          title: 'Chat mendadak dari Kalu',
          summary: 'Aku bawain payung ya',
          targetSkin: 'whatsapp',
        ),
      ];

      final script = buildScriptSkeletonFromOutline(items, cast);
      expect(script, contains('[narasi]'));
      expect(script, contains('Hujan di gerbang kampus'));
      expect(script, contains('---'));
      expect(script, contains('[chat]'));
      expect(script, contains('Kalu: Chat mendadak dari Kalu'));
      expect(script, contains('Aru: Aku bawain payung ya'));
    });

    test('validatePenName accepts up to 120 chars and rejects > 120 chars', () {
      final empty = validatePenName('   ');
      expect(empty.isValid, isTrue);
      expect(empty.normalized, '');

      final exact = validatePenName('A' * 120);
      expect(exact.isValid, isTrue);
      expect(exact.normalized.length, 120);

      final tooLong = validatePenName('B' * 121);
      expect(tooLong.isValid, isFalse);
      expect(tooLong.errorId, isNotNull);
    });

    test('validateAndParseClassicBackupJson validates v1 and rejects invalid inputs', () {
      final validJson = jsonEncode({
        'backup_version': 1,
        'exported_at': '2026-12-03T05:00:00Z',
        'series_title': 'Kota Hujan',
        'episode_title': 'Malam Pertama',
        'episode_number': 2,
        'classic_aspect_ratio': '4:5',
        'classic_settings': {'emoji_style': 'apple'},
        'characters': [
          {'char_key': 'c1', 'display_name': 'Sena'},
          {'char_key': 'c2', 'display_name': 'Kai'},
        ],
        'panels': [
          {'mode': 'chat', 'skin': 'whatsapp', 'doc_json': {}},
          {'mode': 'narration', 'skin': 'novel', 'doc_json': {}},
        ],
      });
      final ok = validateAndParseClassicBackupJson(validJson);
      expect(ok.isValid, isTrue);
      expect(ok.preview, isNotNull);
      expect(ok.preview!.panelCount, 2);
      expect(ok.preview!.characterCount, 2);
      expect(ok.preview!.seriesTitle, 'Kota Hujan');

      // Invalid version
      final badVersion = validateAndParseClassicBackupJson(
        jsonEncode({
          'backup_version': 2,
          'panels': [],
          'characters': [],
        }),
      );
      expect(badVersion.isValid, isFalse);

      // > 5 MB rejected
      final oversized = '{"backup_version":1,"panels":[],"pad":"${'x' * (kClassicBackupMaxBytes + 64)}"}';
      final tooBig = validateAndParseClassicBackupJson(oversized);
      expect(tooBig.isValid, isFalse);

      // > 100 panels rejected
      final tooManyPanels = validateAndParseClassicBackupJson(
        jsonEncode({
          'backup_version': 1,
          'panels': [for (var i = 0; i < 101; i++) {'mode': 'chat'}],
          'characters': [],
        }),
      );
      expect(tooManyPanels.isValid, isFalse);

      // > 40 characters rejected
      final tooManyChars = validateAndParseClassicBackupJson(
        jsonEncode({
          'backup_version': 1,
          'panels': [],
          'characters': [for (var i = 0; i < 41; i++) {'char_key': 'c$i'}],
        }),
      );
      expect(tooManyChars.isValid, isFalse);
    });

    test('mergeModernCharactersNonDestructive never deletes existing IDs', () {
      final existing = [
        {'id': 'owner_1', 'name': 'Raka', 'role': 'owner'},
        {'id': 'friend_1', 'name': 'Nadia', 'role': 'person'},
      ];
      final incoming = [
        {'id': 'owner_1', 'name': 'ShouldNotOverwrite', 'role': 'owner'},
        {'id': 'new_1', 'name': 'Dimas', 'role': 'owner'},
      ];
      final merged = mergeModernCharactersNonDestructive(existing, incoming);
      expect(merged.length, 3);
      expect(merged[0]['id'], 'owner_1');
      expect(merged[0]['name'], 'Raka');
      expect(merged[1]['id'], 'friend_1');
      expect(merged[2]['id'], 'new_1');
      expect(merged[2]['role'], 'person');
    });
  });

  group('Fase 3 widgets at 320px and 390px', () {
    for (final width in const [320.0, 390.0]) {
      testWidgets(
        'ClassicSceneOutlinePanel add, toggle done, and script skeleton at ${width.toInt()}px',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          var items = <ClassicOutlineItem>[
            const ClassicOutlineItem(
              id: 'ol_1',
              title: 'Pertemuan di kafe',
              summary: 'Kopi tumpah di meja.',
              targetSkin: 'whatsapp',
              done: false,
            ),
          ];
          String? generatedScript;

          await tester.pumpWidget(
            _wrapIndonesian(
              StatefulBuilder(
                builder: (ctx, setState) => SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: ClassicSceneOutlinePanel(
                      items: items,
                      cast: const [
                        ClassicCastMember(
                          charKey: 'c1',
                          displayName: 'Sena',
                          isProtagonist: true,
                        ),
                        ClassicCastMember(charKey: 'c2', displayName: 'Kai'),
                      ],
                      onChanged: (next) => setState(() => items = next),
                      onInsertScriptSkeleton: (s) => generatedScript = s,
                    ),
                  ),
                ),
              ),
              theme: ThemeData.dark(useMaterial3: true),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('0/1 adegan selesai'), findsOneWidget);

          // Add a scene
          await tester.enterText(
            find.byKey(const Key('outline_title_input')),
            'Pulang kehujanan',
          );
          await tester.ensureVisible(find.byKey(const Key('outline_add_btn')));
          await tester.tap(find.byKey(const Key('outline_add_btn')));
          await tester.pumpAndSettle();
          expect(items.length, 2);
          expect(find.text('0/2 adegan selesai'), findsOneWidget);

          // Toggle done on first item
          await tester.ensureVisible(find.byKey(const Key('outline_done_ol_1')));
          await tester.tap(find.byKey(const Key('outline_done_ol_1')));
          await tester.pumpAndSettle();
          expect(find.text('1/2 adegan selesai'), findsOneWidget);

          // Tap Jadikan Kerangka Naskah
          await tester.ensureVisible(
            find.byKey(const Key('outline_to_script_btn')),
          );
          await tester.tap(find.byKey(const Key('outline_to_script_btn')));
          await tester.pumpAndSettle();
          expect(generatedScript, isNotNull);
          expect(generatedScript, contains('Pertemuan di kafe'));
          expect(generatedScript, contains('Pulang kehujanan'));
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'ClassicBackupRestoreSheet validates JSON and enforces replace confirmation at ${width.toInt()}px',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          String? restoredMode;
          final sampleBackup = jsonEncode({
            'backup_version': 1,
            'series_title': 'Senja di Stasiun',
            'episode_title': 'Episode 1',
            'episode_number': 1,
            'classic_aspect_ratio': '4:5',
            'characters': [
              {'char_key': 'c1', 'display_name': 'Aru'},
            ],
            'panels': [
              {'mode': 'chat', 'skin': 'whatsapp', 'doc_json': {}},
            ],
          });

          await tester.pumpWidget(
            _wrapIndonesian(
              SingleChildScrollView(
                child: ClassicBackupRestoreSheet(
                  episodeId: 99,
                  episodeTitle: 'Episode 1',
                  restoreBackup: (epId, mode, backup) async {
                    restoredMode = mode;
                    return ApiResponse(
                      success: true,
                      message: 'ok',
                      data: {
                        'data': {
                          'mode': mode,
                          'restored_panels_count': 1,
                          'restored_characters_count': 1,
                          'panels': [
                            {'mode': 'chat', 'skin': 'whatsapp', 'doc_json': {}},
                          ],
                          'characters': [
                            {'char_key': 'c1', 'display_name': 'Aru'},
                          ],
                        },
                      },
                    );
                  },
                ),
              ),
              theme: ThemeData.dark(useMaterial3: true),
            ),
          );
          await tester.pumpAndSettle();

          await tester.enterText(
            find.byKey(const Key('classic_backup_json_input')),
            sampleBackup,
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('classic_backup_preview_card')),
            findsOneWidget,
          );
          expect(find.textContaining('1 slide'), findsOneWidget);

          // Switch to replace mode: submit button must be disabled until checkbox checked
          await tester.ensureVisible(
            find.byKey(const Key('restore_mode_replace')),
          );
          await tester.tap(find.byKey(const Key('restore_mode_replace')));
          await tester.pumpAndSettle();

          final submitBtnBefore = tester.widget<FilledButton>(
            find.byKey(const Key('classic_backup_restore_submit_btn')),
          );
          expect(submitBtnBefore.onPressed, isNull);

          // Check confirmation box
          await tester.ensureVisible(
            find.byKey(const Key('restore_replace_confirm_checkbox')),
          );
          await tester.tap(
            find.byKey(const Key('restore_replace_confirm_checkbox')),
          );
          await tester.pumpAndSettle();

          final submitBtnAfter = tester.widget<FilledButton>(
            find.byKey(const Key('classic_backup_restore_submit_btn')),
          );
          expect(submitBtnAfter.onPressed, isNotNull);

          await tester.ensureVisible(
            find.byKey(const Key('classic_backup_restore_submit_btn')),
          );
          await tester.tap(
            find.byKey(const Key('classic_backup_restore_submit_btn')),
          );
          await tester.pumpAndSettle();

          expect(restoredMode, 'replace');
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'UnifiedCastImportSheet renders sources and triggers non-destructive import at ${width.toInt()}px',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          String? importedSourceType;
          int? importedSourceId;
          List<String>? importedCharKeys;

          await tester.pumpWidget(
            _wrapIndonesian(
              SingleChildScrollView(
                child: UnifiedCastImportSheet(
                  seriesId: 10,
                  targetMode: 'classic',
                  isObsidianDark: width == 320.0,
                  loadSources: () async => ApiResponse(
                    success: true,
                    message: 'ok',
                    data: {
                      'data': {
                        'universes': [
                          {
                            'id': 7,
                            'name': 'Semesta Hujan',
                            'series_count': 2,
                            'character_count': 2,
                          },
                        ],
                        'series': [
                          {
                            'id': 11,
                            'title': 'Seri Tetangga',
                            'au_type': 'modern',
                            'character_count': 3,
                          },
                        ],
                      },
                    },
                  ),
                  loadUniverseCharacters: (universeId) async => ApiResponse(
                    success: true,
                    message: 'ok',
                    data: {
                      'data': {
                        'characters': [
                          {
                            'char_key': 'c_sena',
                            'display_name': 'Sena',
                            'handle': 'senakirana',
                          },
                          {
                            'char_key': 'c_kai',
                            'display_name': 'Kai',
                            'handle': 'kaipratama',
                          },
                        ],
                      },
                    },
                  ),
                  performImport: ({
                    required sourceType,
                    required sourceId,
                    charKeys,
                  }) async {
                    importedSourceType = sourceType;
                    importedSourceId = sourceId;
                    importedCharKeys = charKeys;
                    return ApiResponse(
                      success: true,
                      message: 'ok',
                      data: {
                        'data': {
                          'imported_count': 2,
                          'skipped_count': 0,
                          'characters': [
                            {'char_key': 'c_sena', 'display_name': 'Sena'},
                            {'char_key': 'c_kai', 'display_name': 'Kai'},
                          ],
                        },
                      },
                    );
                  },
                ),
              ),
              theme: width == 320.0
                  ? ThemeData.dark(useMaterial3: true)
                  : AppTheme.buildTheme(
                      preset: AppThemePreset.popPanel,
                      brightness: Brightness.light,
                    ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Semesta Hujan'), findsOneWidget);
          expect(find.text('Sena'), findsOneWidget);
          expect(find.text('Kai'), findsOneWidget);

          await tester.ensureVisible(
            find.byKey(const Key('unified_cast_import_confirm_btn')),
          );
          await tester.tap(
            find.byKey(const Key('unified_cast_import_confirm_btn')),
          );
          await tester.pumpAndSettle();

          expect(importedSourceType, 'universe');
          expect(importedSourceId, 7);
          expect(importedCharKeys, containsAll(['c_sena', 'c_kai']));
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
