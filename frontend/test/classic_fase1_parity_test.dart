import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/author/studio/classic_deretan_slide_view.dart';
import 'package:au_reader/features/author/studio/classic_fase6_logic.dart';
import 'package:au_reader/features/author/studio/classic_profil_pov_view.dart';
import 'package:au_reader/features/author/studio/classic_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _LocaleAuth extends AuthProvider {
  _LocaleAuth(this._code);
  final String _code;
  @override
  String get languageCode => _code;
}

void main() {
  group('Task 1.3: syncAllChatPanelsToPov', () {
    final cast = [
      const ClassicCastMember(
        charKey: 'c_aru',
        displayName: 'Aru',
        defaultTheme: 'dark',
        isProtagonist: true,
        contactAliases: {'c_naya': 'Naya Kampus'},
      ),
      const ClassicCastMember(
        charKey: 'c_naya',
        displayName: 'Naya',
        defaultTheme: 'light',
        contactAliases: {'c_aru': 'Mas Aru'},
      ),
      const ClassicCastMember(
        charKey: 'c_bima',
        displayName: 'Bima',
        defaultTheme: 'auto',
      ),
    ];

    test('syncs chat panels only, flips isMe, applies aliases, updates 1:1 partner & theme, preserves groupName', () {
      final panels = <Map<String, dynamic>>[
        // 1:1 chat panel currently from Aru's POV -> switch to Naya's POV
        {
          'panel_uid': 'p_chat_1',
          'mode': 'chat',
          'skin': 'whatsapp',
          'theme': 'dark',
          'needs_rerender': false,
          'doc_json': {
            'contactId': 'c_naya',
            'isGroup': false,
            'messages': [
              {'id': 'm1', 'senderId': 'c_aru', 'text': 'Halo', 'isMe': true},
              {'id': 'm2', 'senderId': 'c_naya', 'text': 'Hai juga', 'isMe': false},
            ],
          },
        },
        // Group chat panel -> must NOT overwrite groupName
        {
          'panel_uid': 'p_group_2',
          'mode': 'chat',
          'skin': 'whatsapp',
          'theme': 'dark',
          'needs_rerender': false,
          'doc_json': {
            'isGroup': true,
            'groupName': 'Grup Panitia OSPEK',
            'contactId': 'c_bima',
            'messages': [
              {'id': 'm3', 'senderId': 'c_naya', 'text': 'Rapat jam 7 ya', 'isMe': false},
              {'id': 'm4', 'senderId': 'c_bima', 'text': 'Siap!', 'isMe': false},
            ],
          },
        },
        // Non-chat narration panel -> untouched
        {
          'panel_uid': 'p_nar_3',
          'mode': 'narration',
          'skin': 'paper',
          'theme': 'light',
          'needs_rerender': false,
          'doc_json': {'paragraphs': 'Hujan turun deras.'},
        },
      ];

      final res = syncAllChatPanelsToPov(
        panels: panels,
        cast: cast,
        povCharKey: 'c_naya',
        previousPovCharKey: 'c_aru',
      );

      expect(res.changedCount, 2);
      expect(res.changedPanelUids, ['p_chat_1', 'p_group_2']);

      // Panel 1 checks
      final p1 = res.panels[0];
      expect(p1['needs_rerender'], isTrue);
      expect(p1['theme'], 'light');
      final p1Doc = p1['doc_json'] as Map<String, dynamic>;
      expect(p1Doc['contactId'], 'c_aru');
      expect((p1Doc['participantNameOverrides'] as Map)['c_aru'], 'Mas Aru');
      final p1Msgs = (p1Doc['messages'] as List).cast<Map<String, dynamic>>();
      expect(p1Msgs[0]['isMe'], isFalse);
      expect(p1Msgs[1]['isMe'], isTrue);

      // Group panel checks: groupName preserved, isMe flipped
      final p2 = res.panels[1];
      expect(p2['needs_rerender'], isTrue);
      final p2Doc = p2['doc_json'] as Map<String, dynamic>;
      expect(p2Doc['isGroup'], isTrue);
      expect(p2Doc['groupName'], 'Grup Panitia OSPEK');
      final p2Msgs = (p2Doc['messages'] as List).cast<Map<String, dynamic>>();
      expect(p2Msgs[0]['isMe'], isTrue);
      expect(p2Msgs[1]['isMe'], isFalse);

      // Narration panel untouched
      final p3 = res.panels[2];
      expect(p3['needs_rerender'], isFalse);
    });

    test('only marks panels as needing rerender when an actual change occurs', () {
      final alreadySynced = <Map<String, dynamic>>[
        {
          'panel_uid': 'p_done',
          'mode': 'chat',
          'skin': 'whatsapp',
          'theme': 'dark',
          'needs_rerender': false,
          'doc_json': {
            'contactId': 'c_bima',
            'theme': 'dark',
            'participantNameOverrides': {'c_naya': 'Naya Kampus'},
            'messages': [
              {'id': 'm1', 'senderId': 'c_aru', 'text': 'Oke', 'isMe': true},
            ],
          },
        },
      ];

      final res = syncAllChatPanelsToPov(
        panels: alreadySynced,
        cast: cast,
        povCharKey: 'c_aru',
        primaryPartnerKey: 'c_bima',
      );

      expect(res.changedCount, 0);
      expect(res.changedPanelUids, isEmpty);
      expect(res.panels.first['needs_rerender'], isFalse);
    });
  });

  group('Task 1.4: fontScale & Default WA Wallpaper', () {
    test('clampClassicFontScale clamps to [0.80, 1.35] and steps cleanly by 0.05', () {
      expect(clampClassicFontScale(null), 1.0);
      expect(clampClassicFontScale(double.nan), 1.0);
      expect(clampClassicFontScale(double.infinity), 1.0);
      expect(clampClassicFontScale(0.2), 0.80);
      expect(clampClassicFontScale(2.5), 1.35);
      expect(clampClassicFontScale(1.15), 1.15);

      expect(stepClassicFontScale(1.0, 1), 1.05);
      expect(stepClassicFontScale(1.0, -1), 0.95);
      expect(stepClassicFontScale(1.35, 1), 1.35);
      expect(stepClassicFontScale(0.80, -1), 0.80);
    });

    testWidgets('ClassicSlideCanvas applies fontScale to chat, narration, and fase6 canvases', (tester) async {
      // Chat canvas with fontScale 1.25
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'chat',
                skin: 'whatsapp',
                cast: const [ClassicCastMember(charKey: 'c_1', displayName: 'Naya')],
                docJson: const {
                  'contactId': 'c_1',
                  'fontScale': 1.25,
                  'messages': [
                    {'id': 'm1', 'senderId': 'c_1', 'text': 'Halo scaled', 'isMe': false},
                  ],
                },
              ),
            ),
          ),
        ),
      );
      final chatText = tester.widget<Text>(find.text('Halo scaled'));
      expect(chatText.style?.fontSize, closeTo(15.5 * 1.25, 0.01));

      // Narration canvas with fontScale 0.85
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'narration',
                skin: 'paper',
                cast: const [],
                docJson: const {
                  'paragraphs': 'Teks narasi scaled',
                  'fontSize': 'md',
                  'fontScale': 0.85,
                },
              ),
            ),
          ),
        ),
      );
      final narText = tester.widget<Text>(find.text('Teks narasi scaled'));
      expect(narText.style?.fontSize, closeTo(17.0 * 0.85, 0.01));

      // Fase 6 canvas wraps body with scaled MediaQuery when fontScale != 1.0
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'corpo',
                skin: 'gmail_thread',
                cast: const [],
                docJson: const {
                  'subject': 'Laporan Akhir',
                  'fontScale': 1.20,
                  'emails': [
                    {
                      'id': 'e1',
                      'senderName': 'Raka',
                      'recipientLine': 'kepada saya',
                      'timeText': '09:00',
                      'body': 'Isi email scaled',
                    },
                  ],
                },
              ),
            ),
          ),
        ),
      );
      final mqContext = tester.element(find.text('Laporan Akhir'));
      expect(MediaQuery.textScalerOf(mqContext).scale(10), closeTo(12.0, 0.01));
    });

    testWidgets('WhatsApp slide with default_wa inherits defaultWaWallpaperUrl', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'chat',
                skin: 'whatsapp',
                cast: const [ClassicCastMember(charKey: 'c_1', displayName: 'Naya')],
                defaultWaWallpaperUrl: 'https://cdn.altverse.test/wa-bg.jpg',
                docJson: const {
                  'contactId': 'c_1',
                  'wallpaperPreset': 'default_wa',
                  'messages': [],
                },
              ),
            ),
          ),
        ),
      );

      final container = tester.widgetList<Container>(find.byType(Container)).firstWhere(
        (c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).image != null,
      );
      final imgProvider = (container.decoration as BoxDecoration).image!.image as NetworkImage;
      expect(imgProvider.url, 'https://cdn.altverse.test/wa-bg.jpg');
    });
  });

  group('Task 1.5: Promo Toolkit & Export Presets', () {
    test('buildEpisodePromoCopy produces clean bilingual text with no em-dash', () {
      final idCopy = buildEpisodePromoCopy(
        seriesTitle: 'Senja di Stasiun',
        episodeNumber: 3,
        episodeTitle: 'Kereta Terakhir',
        synopsis: 'Dua orang asing bertemu di peron 4.',
        url: 'https://altverse.web.id/series/senja/3',
        isIndonesian: true,
      );
      expect(idCopy, contains('Senja di Stasiun - Part 3: Kereta Terakhir'));
      expect(idCopy, contains('Dua orang asing bertemu di peron 4.'));
      expect(idCopy, contains('https://altverse.web.id/series/senja/3'));
      expect(idCopy.contains('\u2014'), isFalse);

      final enCopy = buildEpisodePromoCopy(
        seriesTitle: 'Dusk at Station',
        episodeNumber: 1,
        episodeTitle: 'Last Train',
        url: 'https://altverse.web.id/series/dusk/1',
        isIndonesian: false,
      );
      expect(enCopy, contains('Read the full episode on Altverse:'));
      expect(enCopy.contains('\u2014'), isFalse);
    });

    test('buildClassicExportFilename formats clean OS-safe filenames', () {
      final clean = buildClassicExportFilename(
        slideIndex: 1,
        episodeNumber: 1,
        episodeTitle: 'Judul Episode',
        seriesTitle: 'Judul Seri',
        ext: 'png',
      );
      expect(clean, '01 - Judul Episode - Part 1 - Judul Seri.png');

      final unsafe = buildClassicExportFilename(
        slideIndex: 12,
        episodeNumber: 2,
        episodeTitle: 'Rahasia: A/B*?"<C>|',
        seriesTitle: 'Seri\u2014Baru...',
        ext: '.JPG',
      );
      expect(unsafe, '12 - Rahasia A B C - Part 2 - Seri-Baru.jpg');
      expect(RegExp(r'[<>:"/\\|?*\u2014]').hasMatch(unsafe), isFalse);
    });

    test('classicExportPresets includes Instagram 4:5, X, and TikTok 9:16', () {
      expect(classicExportPresets.map((p) => p.id).toList(), ['instagram', 'x', 'tiktok']);
      final ig = classicExportPresetById('instagram');
      expect(ig.aspectRatio, '4:5');
      expect(ig.width, 1080);
      expect(ig.height, 1350);
      expect(ig.maxSlidesPerBatch, 20);

      final tt = classicExportPresetById('tiktok');
      expect(tt.aspectRatio, '9:16');
      expect(tt.height, 1920);
    });

    test('buildPromoPackZipBytes supports clean OS-safe filenames', () {
      final zipBytes = ClassicFase6Logic.buildPromoPackZipBytes(
        seriesTitle: 'Judul Seri',
        episodeTitle: 'Judul Episode',
        episodeNumber: 1,
        useCleanFilenames: true,
        slides: [
          ClassicPromoSlideBytes(
            index: 1,
            mimeType: 'image/png',
            bytes: Uint8List.fromList([1, 2, 3]),
          ),
        ],
      );
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final names = archive.files.map((f) => f.name).toList();
      expect(names, contains('01 - Judul Episode - Part 1 - Judul Seri.png'));
    });

    testWidgets('ClassicProfilPovView exposes POV sync card and triggers callback', (tester) async {
      final auth = _LocaleAuth('id');
      addTearDown(auth.dispose);

      String? syncedPov;
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              backgroundColor: const Color(0xFF0D0F14),
              body: ClassicProfilPovView(
                characters: const [
                  ClassicCastMember(charKey: 'c_aru', displayName: 'Aru', isProtagonist: true),
                  ClassicCastMember(charKey: 'c_naya', displayName: 'Naya'),
                ],
                chatSlideCount: 3,
                onSaveCharacter: (_, _) async {},
                onDeleteCharacter: (_) async {},
                onPickAvatar: () async => null,
                onSyncAllChatsToPov: (pov, partner) async {
                  syncedPov = pov;
                },
                onPickDefaultWaWallpaper: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('classic_pov_episode_sync_card')), findsOneWidget);
      expect(find.byKey(const Key('classic_default_wa_wallpaper_card')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('classic_sync_all_chats_pov_btn')));
      await tester.tap(find.byKey(const Key('classic_sync_all_chats_pov_btn')));
      await tester.pumpAndSettle();
      expect(syncedPov, 'c_aru');
    });

    testWidgets('ClassicDeretanSlideView renders Export presets sheet and cancellable progress banner', (tester) async {
      final auth = _LocaleAuth('id');
      addTearDown(auth.dispose);

      var cancelled = false;
      String? exportedPreset;

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              backgroundColor: const Color(0xFF0D0F14),
              body: ClassicDeretanSlideView(
                panels: const [
                  {
                    'mode': 'narration',
                    'skin': 'paper',
                    'theme': 'light',
                    'doc_json': {'paragraphs': 'Slide 1'},
                  },
                ],
                selectedIdx: 0,
                cast: const [],
                aspectRatio: '4:5',
                watermarkText: 'Altverse',
                targetSlides: 20,
                seriesTitle: 'Seri Uji',
                episodeTitle: 'Episode Uji',
                episodeNumber: 1,
                isExporting: true,
                exportCurrent: 1,
                exportTotal: 4,
                onCancelExport: () => cancelled = true,
                onExportWithPreset: (_, _, presetId) => exportedPreset = presetId,
                onChangeTargetSlides: (_) {},
                onSelectSlide: (_) {},
                onOpenAddPicker: () {},
                onDeleteSlide: (_) {},
                onDeleteMultipleSlides: (_) {},
                onMoveOverflow: () {},
                isMovingOverflow: false,
                onExportSelected: (_, _) {},
                onShareToXGroup: (_, _, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Membuat gambar 1 / 4...'), findsOneWidget);
      await tester.tap(find.byKey(const Key('classic_export_cancel_btn')));
      expect(cancelled, isTrue);

      // Re-mount not exporting so we can open the Export presets sheet
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              backgroundColor: const Color(0xFF0D0F14),
              body: ClassicDeretanSlideView(
                panels: const [
                  {
                    'mode': 'narration',
                    'skin': 'paper',
                    'theme': 'light',
                    'doc_json': {'paragraphs': 'Slide 1'},
                  },
                ],
                selectedIdx: 0,
                cast: const [],
                aspectRatio: '4:5',
                watermarkText: 'Altverse',
                targetSlides: 20,
                seriesTitle: 'Seri Uji',
                episodeTitle: 'Episode Uji',
                episodeNumber: 1,
                isExporting: false,
                onExportWithPreset: (_, _, presetId) => exportedPreset = presetId,
                onChangeTargetSlides: (_) {},
                onSelectSlide: (_) {},
                onOpenAddPicker: () {},
                onDeleteSlide: (_) {},
                onDeleteMultipleSlides: (_) {},
                onMoveOverflow: () {},
                isMovingOverflow: false,
                onExportSelected: (_, _) {},
                onShareToXGroup: (_, _, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('classic_export_presets_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('export_preset_instagram')), findsOneWidget);
      expect(find.byKey(const Key('export_preset_x')), findsOneWidget);
      expect(find.byKey(const Key('export_preset_tiktok')), findsOneWidget);

      await tester.tap(find.byKey(const Key('export_preset_tiktok')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_sheet_run_btn')));
      await tester.pumpAndSettle();
      expect(exportedPreset, 'tiktok');
    });
  });
}
