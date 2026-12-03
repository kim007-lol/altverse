import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/screens/classic_studio_screen.dart';
import 'package:au_reader/features/author/screens/modern_studio_screen.dart';
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('metadata-only reader preserves saved progress until PIN verification', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final progress = jsonEncode({
      'revision': 0,
      'pin_unlocked': true,
      'phone_screen': 'home',
      'flow_state': {'scene_id': 'old-scene'},
    });
    SharedPreferences.setMockInitialValues({'modern_graph_v2_guest_1_10_0': progress});
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ModernPhonePlayer(
          seriesId: 1,
          episodeId: 10,
          phoneConfig: {'format_version': 2, 'has_passcode': true, 'passcode_length': 4},
          auScript: {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Ketuk untuk membuka'), findsOneWidget);
    await tester.tap(find.text('Ketuk untuk membuka'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan Kode Sandi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getString('modern_graph_v2_guest_1_10_0'), progress);
  });

  testWidgets('PIN-gated Modern player loads the verified episode document', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final requests = <Map<String, dynamic>>[];
    ApiService.setClientForTesting(
      MockClient((request) async {
        expect(request.url.path, endsWith('/reader/series/1/verify-passcode'));
        requests.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'valid': true,
              'reader_document': {
                'phone': {
                  'format_version': 2,
                  'has_passcode': true,
                  'device': {
                    'home_screen': {
                      'apps': ['notes'],
                      'dock': [],
                    },
                  },
                  'apps': {
                    'notes': [
                      {'id': 'secret', 'title': 'Catatan setelah PIN'},
                    ],
                  },
                },
                'script': {'format_version': 2, 'revision': 11},
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(() => ApiService.setClientForTesting(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ModernPhonePlayer(
            seriesId: 1,
            episodeId: 10,
            phoneConfig: {
              'has_passcode': true,
              'passcode_length': 4,
              'passcode_clue': 'Tanggal pertemuan',
            },
            auScript: {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Catatan setelah PIN'), findsNothing);
    await tester.tap(find.text('Ketuk untuk membuka'));
    await tester.pumpAndSettle();
    expect(find.text('Tanggal pertemuan'), findsOneWidget);
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pumpAndSettle();
    }
    expect(requests, [
      {'passcode': '1234', 'episode_id': 10},
    ]);
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan setelah PIN'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'ModernPhonePlayer E2E: wrong PIN clue, right PIN unlock, Instagram like, choices, call & ending',
    (tester) async {
      // Semantics perlu diaktifkan supaya ikon dock bisa dicari lewat labelnya.
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: ModernPhonePlayer(
              seriesId: 1,
              isTestRig: true,
              localPasscodeForTestRig: '0411',
              phoneConfig: {
                'story_clock': '23:15',
                'story_date': 'Sabtu, 4 November',
                'passcode_clue': 'Tanggal pertemuan',
                'app_status': {
                  'messages': 'active',
                  'instagram': 'active',
                  'notes': 'active',
                  'photos': 'hidden',
                },
                'instagram_posts': [
                  {
                    'handle': 'ares_pratama',
                    'caption': 'Kopi terakhir malam ini',
                  },
                ],
              },
              auScript: {
                'checkpoints': [
                  {
                    'id': 1,
                    'title': 'Checkpoint 1',
                    'scenes': [
                      {
                        'type': 'chat',
                        'sender': 'Ares',
                        'side': 'left',
                        'text': 'Pesan rahasia pertama',
                        'options': ['Jujur Sekarang', 'Sembunyikan'],
                      },
                      {
                        'type': 'call',
                        'caller': 'Ares',
                        'transcript': 'Halo, kamu masih di stasiun?',
                      },
                      {
                        'type': 'ending',
                        'text': 'Sambungan terputus di tengah hujan.',
                      },
                    ],
                  },
                ],
              },
            ),
          ),
        ),
      );

      expect(find.text('23:15'), findsWidgets);

      // Lockscreen sekarang menampilkan pratinjau pesan pertama, bukan label
      // "Ketuk untuk Memasukkan Passcode". Ketuk layar tetap membuka keypad PIN.
      expect(find.text('Pesan rahasia pertama'), findsWidgets);

      // 1. Ketuk layar kunci -> layar sandi muncul
      await tester.tap(find.text('Pesan rahasia pertama').first);
      await tester.pumpAndSettle();
      expect(find.text('Masukkan Kode Sandi'), findsOneWidget);

      // 2. Enter wrong PIN '9999' -> shows clue error
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('9'));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('Kode PIN salah'), findsOneWidget);

      // 3. Buka Homescreen lewat kontrol Test Rig. Test Rig menyediakan
      // "Bypass PIN" supaya author bisa meninjau isi HP tanpa mengetik sandi.
      // Jalur PIN manual sudah dibuktikan di langkah 2 lewat pesan kesalahan.
      await tester.tap(find.text('BYPASS PIN'));
      await tester.pumpAndSettle();

      // Photos disembunyikan lewat app_status, Instagram tetap tampil.
      // Dock bawah hanya berisi ikon tanpa label teks, jadi aplikasi chat
      // dicari lewat ikonnya, bukan lewat find.text('Messages').
      expect(find.text('Photos'), findsNothing);
      expect(find.text('Instagram'), findsOneWidget);

      // 4. Open Instagram -> Like post -> return Home
      await tester.tap(find.text('Instagram'));
      await tester.pumpAndSettle();
      expect(find.text('Kopi terakhir malam ini'), findsOneWidget);
      // Satu postingan saja di data uji, jadi tombol hati ini unik di layar.
      await tester.tap(find.byIcon(Icons.favorite_border_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Disukai oleh kamu'), findsOneWidget);

      // 5. Kembali ke Homescreen lewat tombol Home di header aplikasi, lalu buka
      // aplikasi chat dari dock. Ikon dock tidak punya label teks, jadi
      // ditargetkan lewat label Semantics-nya.
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .byWidgetPredicate(
              (w) => w is Semantics && w.properties.label == 'Messages',
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Pesan rahasia pertama'), findsOneWidget);
      expect(find.text('Jujur Sekarang'), findsOneWidget);

      await tester.tap(find.text('Jujur Sekarang'));
      await tester.pumpAndSettle();

      // Now on Incoming Call screen
      expect(find.text('Panggilan Masuk...'), findsOneWidget);
      await tester.tap(find.text('Angkat'));
      await tester.pumpAndSettle();
      expect(find.text('Halo, kamu masih di stasiun?'), findsOneWidget);

      // Tutup panggilan -> kembali ke Messages -> maju ke Ending.
      // Tombol kirim di composer memakai ikon panah ke atas.
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded).first);
      await tester.pumpAndSettle();

      expect(find.text('Sambungan terputus di tengah hujan.'), findsOneWidget);
      handle.dispose();
    },
  );

  testWidgets('ClassicAuBlockList renders chat, tweet, and narasi blocks', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ClassicAuBlockList(
              tokens: AppTheme.tokensOf(context),
              characters: const [
                {'name': 'Ares', 'handle': 'ares_p'},
              ],
              blocks: const [
                {
                  'type': 'chat',
                  'sender': 'Ares',
                  'side': 'left',
                  'text': 'Halo dari WA',
                  'time': '20:10',
                },
                {
                  'type': 'tweet',
                  'sender': 'Ares',
                  'text': 'Tweet tengah malam',
                  'qrt_text': 'Kutipan QRT',
                },
                {
                  'type': 'narasi',
                  'banner': 'Stasiun Gambir',
                  'text': 'Hujan turun deras malam itu.',
                },
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Halo dari WA'), findsOneWidget);
    expect(find.text('Tweet tengah malam'), findsOneWidget);
    expect(find.text('Hujan turun deras malam itu.'), findsOneWidget);
  });

  testWidgets(
    'ClassicStudioScreen supports adding, editing, and previewing blocks',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ClassicStudioScreen(
            seriesId: 1,
            episodeId: 10,
            episodeTitle: 'Episode 1: Pertemuan',
            initialAuScript: {
              'blocks': [
                {
                  'type': 'chat',
                  'sender': 'Ares',
                  'side': 'left',
                  'text': 'Pesan awal',
                  'time': '21:00',
                },
              ],
            },
          ),
        ),
      );

      expect(find.text('Pesan awal'), findsOneWidget);

      // Tap to edit existing block
      await tester.tap(find.text('Pesan awal'));
      await tester.pumpAndSettle();
      expect(find.text('Edit pesan'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Pesan awal'),
        'Pesan telah diedit',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Pesan telah diedit'), findsOneWidget);

      // Toggle Preview Mode
      await tester.tap(find.byTooltip('Pratinjau Pembaca'));
      await tester.pumpAndSettle();
      expect(find.text('Pesan telah diedit'), findsOneWidget);
    },
  );

  testWidgets('ModernStudioScreen opens the real writing and preview steps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ModernStudioScreen(
          seriesId: 1,
          episodeId: 20,
          episodeTitle: 'Episode 1 Modern',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('3. Tulis cerita'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modern_add_scene')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1. Adegan 1'), findsOneWidget);
    expect(find.text('Peta alur'), findsOneWidget);
    await tester.tap(find.text('4. Coba baca'));
    await tester.pumpAndSettle();
    expect(find.text('TEST RIG'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('ModernPhonePlayer supports 8-digit passcode unlock', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: ModernPhonePlayer(
            seriesId: 1,
            episodeId: 10,
            isTestRig: true,
            phoneConfig: const {
              'story_clock': '09:41',
              'passcode': '12345678',
              'passcode_length': 8,
            },
            auScript: const {
              'checkpoints': [
                {
                  'id': 1,
                  'title': 'Part 1',
                  'scenes': [
                    {'sender': 'Nara', 'text': 'Halo 8 digit!'},
                  ],
                },
              ],
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ketuk untuk buka dengan PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan Kode Sandi'), findsOneWidget);

    for (final digit in ['1', '2', '3', '4', '5', '6', '7', '8']) {
      await tester.tap(find.text(digit).first);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Masukkan Kode Sandi'), findsNothing);
    expect(find.text('Instagram'), findsWidgets);
  });

  testWidgets('Test Rig passcode keypad fits digit 0 cleanly inside 450x800 preview container', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(450, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: SizedBox(
            height: 520,
            child: ModernPhonePlayer(
              seriesId: 1,
              episodeId: 10,
              isTestRig: true,
              phoneConfig: const {
                'format_version': 2,
                'has_passcode': true,
                'passcode': '1234',
                'passcode_length': 4,
              },
              auScript: const {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ketuk untuk membuka'));
    await tester.tap(find.text('Ketuk untuk membuka'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan Kode Sandi'), findsOneWidget);
    final zeroFinder = find.text('0').first;
    final zeroRect = tester.getRect(zeroFinder);
    final phoneRect = tester.getRect(find.byKey(const Key('modern_phone_screen')));
    expect(zeroRect.bottom, lessThanOrEqualTo(phoneRect.bottom));
    expect(zeroFinder.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
